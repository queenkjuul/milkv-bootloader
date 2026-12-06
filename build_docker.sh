DIR=$PWD
cd scripts
docker build -t builder .
cd $DIR